import QtQuick
import BCShell

// Aplicaciones (segundo icono del Dock / F4), calcado de macOS 27 Golden Gate: no ocupa la pantalla entera.
// Arriba, una barra de búsqueda en pastilla (520 pt); debajo, un panel de vidrio de 842×520 con las categorías en
// pastillas y la cuadrícula de 7 columnas (iconos de 62, nombre de 13) que se desplaza en vertical.
Item {
    id: lp
    anchors.fill: parent
    // Escala de la interfaz, reducida si la pantalla es pequeña (que el panel quepa entero sin tapar el Dock)
    readonly property real s: Math.min(Theme.s, (width - 40) / 842, (height - 190) / 618)
    function px(v) { return Math.round(v * s) }
    property var all: []
    property string cat: ""
    readonly property var apps: cat === "" ? all : all.filter(a => a.category === cat)
    readonly property int cols: 7
    // ---- Carpetas (como el Launchpad de macOS) ----------------------------------------------------------------
    // Arrastrar una app sobre otra crea una carpeta; sobre una carpeta, la añade; fuera de la carpeta abierta, la saca.
    // Se guardan en Ajustes (carpetasApps). Con búsqueda o categoría, la lista es plana.
    readonly property var catNames: ({ utilidades: qsTr("Utilidades"), productividad: qsTr("Productividad"), creatividad: qsTr("Creatividad"),
                                       internet: qsTr("Internet"), desarrollo: qsTr("Desarrollo"), juegos: qsTr("Juegos"), sistema: qsTr("Sistema") })
    readonly property var folders: { try { const f = JSON.parse(Settings.launchpadFolders || "[]"); return Array.isArray(f) ? f : [] } catch (e) { return [] } }
    readonly property bool flat: field.text !== "" || cat !== ""
    readonly property var byId: { const m = {}; for (const a of all) m[a.id] = a; return m }
    readonly property var items: {
        if (flat) return apps.map(a => ({ kind: "app", app: a, name: a.name }))
        const inF = {}, out = []
        folders.forEach((f, i) => {
            const fa = (f.apps || []).map(id => byId[id]).filter(a => a !== undefined)
            for (const a of fa) inF[a.id] = true
            if (fa.length) out.push({ kind: "folder", index: i, name: f.name || qsTr("Carpeta"), apps: fa })
        })
        for (const a of all) if (!inF[a.id]) out.push({ kind: "app", app: a, name: a.name })
        return out.sort((x, y) => x.name.localeCompare(y.name))
    }
    // Una carpeta con una sola app desaparece (la app vuelve a la cuadrícula), como en macOS
    function saveFolders(list) { Settings.launchpadFolders = JSON.stringify(list.filter(f => (f.apps || []).length > 1)) }
    function withoutApp(list, id) { return list.map(f => ({ name: f.name, apps: (f.apps || []).filter(x => x !== id) })) }
    // Arrastre
    property var dragApp: null            // app que se arrastra
    property point dragPos: Qt.point(0, 0)
    property var hoverTarget: null        // elemento (app o carpeta) bajo el puntero
    property int dragFromFolder: -1
    function startDrag(app, fromFolder) { dragApp = app; dragFromFolder = fromFolder; hoverTarget = null; editing = true }
    function endDrag() {
        const app = dragApp, t = hoverTarget
        dragApp = null; hoverTarget = null
        if (!app) return
        let list = folders.map(f => ({ name: f.name, apps: (f.apps || []).slice() }))
        if (t && t.kind === "folder") {
            list = withoutApp(list, app.id); list[t.index].apps.push(app.id)
        } else if (t && t.kind === "app" && t.app.id !== app.id) {
            list = withoutApp(list, app.id)
            list.push({ name: catNames[t.app.category] || qsTr("Carpeta"), apps: [t.app.id, app.id] })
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
    NumberAnimation { id: folderAnim; target: lp; property: "folderT"; duration: Theme.d(260); easing.type: Theme.easeEmphasized
                      onFinished: if (lp.folderT === 0) lp.openFolder = -1 }
    function renameFolder(i, name) {
        const list = folders.map(f => ({ name: f.name, apps: (f.apps || []).slice() }))
        if (!list[i]) return
        list[i].name = name.trim() || list[i].name; saveFolders(list)
    }
    signal launch(string id, string name)
    signal done()
    function reset() { editing = false; removing = null; openFolder = -1; folderT = 0; dragApp = null; field.text = ""; cat = ""; all = Apps.search(""); pager.currentIndex = 0; field.forceActiveFocus() }
    // Mantener pulsado un icono: los iconos tiemblan y las apps Flatpak muestran ✕ para borrarlas (como las de la App
    // Store en macOS). Clic fuera o Esc: termina.
    property bool editing: false
    property var removing: null
    Keys.onEscapePressed: { if (removing) removing = null; else if (openFolder >= 0) closeFolder(); else if (editing) editing = false; else done() }
    function removeApp(a) {
        removing = null
        const id = a.id.replace(/\.desktop$/, "")
        Launcher.run("flatpak", ["uninstall", "-y", "--noninteractive", id])
        all = all.filter(x => x.id !== a.id)
        reloadSoon.restart()
    }
    Timer { id: reloadSoon; interval: 6000; onTriggered: { Apps.reload(); lp.all = Apps.search(field.text) } }

    // Fondo: el escritorio desenfocado a pantalla completa con un velo muy ligero (Golden Gate); aparece con el
    // fundido del propio Launchpad. Recorte precalculado (GlassProvider): sin coste extra por fotograma.
    Glass { anchors.fill: parent; radius: 0; shadow: false; rim: false; tintBoost: (Theme.dark ? 0.10 : 0.14) - Theme.glassOpacity }
    // Clic fuera: se cierra (el escritorio se ve detrás, desenfocado); en modo edición, solo termina la edición
    MouseArea { anchors.fill: parent; onClicked: { if (lp.editing) { lp.editing = false; lp.removing = null } else lp.done() } }

    property real zoom: 1
    onVisibleChanged: if (visible) { zoomOut.stop(); zoom = 0.94; zoomIn.restart() }
    NumberAnimation { id: zoomIn; target: lp; property: "zoom"; to: 1; duration: Theme.d(Theme.durLaunchpad); easing.type: Theme.easeEmphasized }
    function leave() { zoomIn.stop(); zoomOut.restart() }
    NumberAnimation { id: zoomOut; target: lp; property: "zoom"; to: 0.96; duration: Theme.d(200); easing.type: Easing.InCubic }

    Item {
        id: box
        width: px(842); height: px(84) + px(14) + px(520)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(px(40), (parent.height - height) / 2 - px(40))
        scale: lp.zoom
        // Con una carpeta abierta, el resto se atenúa (como macOS)
        opacity: 1 - 0.6 * lp.folderT
        MouseArea { anchors.fill: parent }   // no cerrar al pulsar dentro

        // Barra de búsqueda
        Item {
            id: search
            anchors.horizontalCenter: parent.horizontalCenter
            width: px(520); height: px(84)
            Glass { anchors.fill: parent; radius: height / 2; tintBoost: 0.55 }
            Icon { x: px(32); anchors.verticalCenter: parent.verticalCenter; name: "view-app-grid-symbolic"; size: px(24); color: Theme.labelSecondary }
            TextInput {
                cursorDelegate: TextCursor {}
                id: field; x: px(74); width: parent.width - px(110); anchors.verticalCenter: parent.verticalCenter
                color: Theme.label; font.family: Theme.font; font.pixelSize: px(22); font.letterSpacing: Theme.track(px(22)); focus: true; selectionColor: Theme.selection
                onTextChanged: { lp.all = Apps.search(text); pager.currentIndex = 0 }
                Keys.onEscapePressed: { if (lp.openFolder >= 0) lp.closeFolder(); else lp.done() }
                Keys.onReturnPressed: if (lp.apps.length) lp.launch(lp.apps[0].id, lp.apps[0].name)
                Text { visible: !parent.text; text: qsTr("Aplicaciones"); color: Theme.labelSecondary; font: parent.font }
            }
        }

        // Panel con categorías y cuadrícula
        Item {
            id: panel
            y: search.height + px(14); width: parent.width; height: px(520)
            Glass { anchors.fill: parent; radius: px(40); tintBoost: 0.35 }
            Flickable {
                id: chipsFlick
                x: px(18); y: px(18); width: parent.width - px(36); height: px(32)
                contentWidth: chips.width; clip: true; boundsBehavior: Flickable.StopAtBounds
                Row {
                    id: chips; spacing: px(8)
                    Repeater {
                        model: [ { k: "", t: qsTr("Todas") }, { k: "utilidades", t: qsTr("Utilidades") }, { k: "productividad", t: qsTr("Productividad") },
                                 { k: "creatividad", t: qsTr("Creatividad") }, { k: "internet", t: qsTr("Internet") }, { k: "desarrollo", t: qsTr("Desarrollo") },
                                 { k: "juegos", t: qsTr("Juegos") }, { k: "sistema", t: qsTr("Sistema") } ]
                        Rectangle {
                            required property var modelData
                            visible: modelData.k === "" || lp.all.some(a => a.category === modelData.k)
                            width: visible ? ct.implicitWidth + px(24) : 0; height: px(30); radius: height / 2
                            color: lp.cat === modelData.k ? (Theme.dark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0, 0, 0, 0.14))
                                                         : (Theme.dark ? Qt.rgba(1, 1, 1, cm.containsMouse ? 0.16 : 0.08) : Qt.rgba(0, 0, 0, cm.containsMouse ? 0.08 : 0.04))
                            Text { id: ct; anchors.centerIn: parent; text: modelData.t; color: Theme.label
                                   font.family: Theme.font; font.pixelSize: px(14); font.weight: Font.Medium }
                            MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; onClicked: { lp.cat = modelData.k; pager.currentIndex = 0 } }
                        }
                    }
                }
            }
            // Páginas como el Launchpad de macOS: se pasa de una en una (rueda, panel táctil o puntos) con un
            // deslizamiento suave
            Item {
                id: grid
                x: px(18); y: px(64); width: parent.width - px(36); height: parent.height - px(72) - px(22)
                readonly property real cellW: width / lp.cols
                readonly property real cellH: px(104)
                readonly property int rowsPerPage: Math.max(1, Math.floor(height / cellH))
                readonly property int perPage: lp.cols * rowsPerPage
                readonly property int pages: Math.max(1, Math.ceil(lp.items.length / perPage))
                ListView {
                    id: pager
                    anchors.fill: parent
                    orientation: ListView.Horizontal
                    snapMode: ListView.SnapOneItem
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    highlightMoveDuration: Theme.d(320)
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    interactive: lp.dragApp === null
                    model: grid.pages
                    delegate: Item {
                        required property int index
                        width: pager.width; height: pager.height
                        Grid {
                            columns: lp.cols
                            Repeater {
                                model: lp.items.slice(index * grid.perPage, (index + 1) * grid.perPage)
                                delegate: Item {
                                    id: cell
                                    required property var modelData
                                    required property int index
                                    readonly property bool isFolder: modelData.kind === "folder"
                                    width: grid.cellW; height: grid.cellH
                                    // Destino del arrastre: el puntero está sobre el icono (no sobre el hueco)
                                    readonly property bool dropHere: lp.dragApp !== null && !(modelData.kind === "app" && modelData.app.id === lp.dragApp.id)
                                                                     && lp.openFolder < 0 && ic.contains(ic.mapFromItem(lp, lp.dragPos.x, lp.dragPos.y))
                                    onDropHereChanged: { if (dropHere) lp.hoverTarget = modelData; else if (lp.hoverTarget === modelData) lp.hoverTarget = null }
                                    // Temblor de macOS: giro leve alterno, desfasado entre iconos vecinos
                                    SequentialAnimation on rotation {
                                        running: lp.editing && !Theme.reduced && !cell.dropHere; loops: Animation.Infinite
                                        NumberAnimation { to: cell.index % 2 ? 1.6 : -1.6; duration: 110; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: cell.index % 2 ? -1.6 : 1.6; duration: 110; easing.type: Easing.InOutSine }
                                    }
                                    Connections { target: lp; function onEditingChanged() { if (!lp.editing) cell.rotation = 0 } }
                                    // Al pasar una app por encima, aparece el fondo de carpeta (como macOS)
                                    Rectangle {
                                        anchors.centerIn: ic; width: ic.width + px(12); height: width; radius: px(18)
                                        color: Theme.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.10)
                                        opacity: cell.dropHere && !cell.isFolder ? 1 : 0; scale: cell.dropHere ? 1.12 : 0.9
                                        Behavior on opacity { NumberAnimation { duration: Theme.d(160) } }
                                        Behavior on scale { NumberAnimation { duration: Theme.d(200); easing.type: Easing.OutBack } }
                                    }
                                    Item {
                                        id: ic; anchors.horizontalCenter: parent.horizontalCenter; y: px(6)
                                        width: px(62); height: width
                                        opacity: lp.dragApp !== null && !cell.isFolder && cell.modelData.app.id === lp.dragApp.id ? 0.25 : 1
                                        scale: cell.dropHere ? (cell.isFolder ? 1.14 : 0.86) : (am.pressed ? 0.9 : (am.containsMouse ? 1.04 : 1))
                                        Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durHover); easing.type: Theme.easeStandard } }
                                        Image {
                                            visible: !cell.isFolder; anchors.fill: parent
                                            sourceSize: Qt.size(128, 128); smooth: true; mipmap: true; asynchronous: true
                                            source: cell.isFolder ? "" : (cell.modelData.app.iconPath ? "file://" + cell.modelData.app.iconPath
                                                    : (Quick.iconPath("application-x-executable") !== "" ? "file://" + Quick.iconPath("application-x-executable") : "qrc:/BCShell/apps/text-x-script.svg"))
                                        }
                                        LiveIcon { visible: live && !cell.isFolder; anchors.fill: parent; appId: cell.isFolder ? "" : (cell.modelData.app.id || "") }
                                        // Carpeta: cuadro translúcido con hasta 9 iconos en miniatura (3×3)
                                        Rectangle {
                                            visible: cell.isFolder; anchors.fill: parent; radius: px(15)
                                            color: Theme.dark ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.6)
                                            border.width: 1; border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.06)
                                            Grid {
                                                anchors.centerIn: parent; columns: 3; spacing: px(2)
                                                Repeater {
                                                    model: cell.isFolder ? cell.modelData.apps.slice(0, 9) : []
                                                    Image { required property var modelData; width: px(16); height: width; smooth: true; mipmap: true; asynchronous: true
                                                            sourceSize: Qt.size(48, 48); source: modelData.iconPath ? "file://" + modelData.iconPath : "" }
                                                }
                                            }
                                        }
                                    }
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.top: ic.bottom; anchors.topMargin: px(8); width: parent.width - px(8)
                                           horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: cell.modelData.name; color: Theme.label
                                           font.family: Theme.font; font.pixelSize: px(13) }
                                    MouseArea {
                                        id: am; anchors.fill: parent; hoverEnabled: true; preventStealing: lp.dragApp !== null
                                        property point p0
                                        onPressed: (m) => p0 = Qt.point(m.x, m.y)
                                        onPositionChanged: (m) => {
                                            if (!pressed || cell.isFolder) return
                                            if (lp.dragApp === null && Math.hypot(m.x - p0.x, m.y - p0.y) > 8) { preventStealing = true; lp.startDrag(cell.modelData.app, -1) }
                                            if (lp.dragApp !== null) lp.dragPos = mapToItem(lp, m.x, m.y)
                                        }
                                        onReleased: if (lp.dragApp !== null) lp.endDrag()
                                        onCanceled: if (lp.dragApp !== null) lp.endDrag()
                                        onClicked: {
                                            if (cell.isFolder) { lp.openFolderAt(cell.modelData.index, ic.mapToItem(lp, ic.width / 2, ic.height / 2)); return }
                                            if (lp.editing) return
                                            lp.launch(cell.modelData.app.id, cell.modelData.app.name)
                                        }
                                        onPressAndHold: if (lp.dragApp === null) lp.editing = true
                                    }
                                    // ✕ para borrar (solo apps Flatpak)
                                    Rectangle {
                                        visible: lp.editing && !cell.isFolder && cell.modelData.app.flatpak === true
                                        x: ic.x - px(6); y: ic.y - px(6); width: px(22); height: width; radius: width / 2
                                        color: Theme.dark ? "#5A5A5E" : "#8E8E93"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.25)
                                        Text { anchors.centerIn: parent; text: "✕"; color: "white"; font.pixelSize: px(11); font.weight: Font.Bold }
                                        MouseArea { anchors.fill: parent; anchors.margins: -px(4); onClicked: lp.removing = cell.modelData.app }
                                    }
                                }
                            }
                        }
                    }
                    // Rueda o panel táctil: una página por gesto
                    property real wheelAcc: 0
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: (ev) => {
                            const d = Math.abs(ev.angleDelta.x) > Math.abs(ev.angleDelta.y) ? ev.angleDelta.x : ev.angleDelta.y
                            pager.wheelAcc += d
                            if (pager.wheelAcc <= -120) { pager.incrementCurrentIndex(); pager.wheelAcc = 0 }
                            else if (pager.wheelAcc >= 120) { pager.decrementCurrentIndex(); pager.wheelAcc = 0 }
                        }
                    }
                }
            }
            // Puntos de página
            Row {
                visible: grid.pages > 1
                anchors.horizontalCenter: grid.horizontalCenter; anchors.top: grid.bottom; anchors.topMargin: px(6)
                spacing: px(9)
                Repeater {
                    model: grid.pages
                    Rectangle {
                        required property int index
                        width: px(7); height: width; radius: width / 2
                        color: Theme.label; opacity: pager.currentIndex === index ? 0.9 : 0.3
                        Behavior on opacity { NumberAnimation { duration: Theme.d(160) } }
                        MouseArea { anchors.fill: parent; anchors.margins: -px(5); onClicked: pager.currentIndex = parent.index }
                    }
                }
            }
            Text { visible: lp.apps.length === 0; anchors.centerIn: grid; text: qsTr("Sin resultados"); color: Theme.labelSecondary
                   font.family: Theme.font; font.pixelSize: px(15) }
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
            horizontalAlignment: TextInput.AlignHCenter; color: Theme.label; selectionColor: Theme.selection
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
                        sourceSize: Qt.size(128, 128); smooth: true; mipmap: true; asynchronous: true
                        source: fc.modelData.iconPath ? "file://" + fc.modelData.iconPath : "file://" + Quick.iconPath("application-x-executable")
                        opacity: lp.dragApp !== null && lp.dragApp.id === fc.modelData.id ? 0.25 : 1
                        scale: fma.pressed ? 0.9 : (fma.containsMouse ? 1.04 : 1)
                        Behavior on scale { NumberAnimation { duration: Theme.d(Theme.durHover) } }
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; anchors.top: fic.bottom; anchors.topMargin: px(8); width: parent.width - px(8)
                           horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: fc.modelData.name; color: Theme.label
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
        visible: lp.dragApp !== null
        width: px(68); height: width; x: lp.dragPos.x - width / 2; y: lp.dragPos.y - height / 2
        sourceSize: Qt.size(128, 128); smooth: true; mipmap: true; opacity: 0.92
        source: lp.dragApp && lp.dragApp.iconPath ? "file://" + lp.dragApp.iconPath : ""
    }

    // Confirmación al borrar (como macOS)
    Rectangle {
        visible: lp.removing !== null
        anchors.centerIn: parent
        width: px(300); height: dcol.height + px(32); radius: px(18)
        color: Theme.popupFill; border.width: 1; border.color: Theme.hairline
        MouseArea { anchors.fill: parent }
        Column {
            id: dcol; x: px(16); y: px(16); width: parent.width - px(32); spacing: px(12)
            Text { width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.label
                   font.family: Theme.font; font.pixelSize: px(14); font.weight: Font.Bold
                   text: lp.removing ? qsTr("¿Eliminar «%1»?").arg(lp.removing.name) : "" }
            Text { width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Theme.labelSecondary
                   font.family: Theme.font; font.pixelSize: px(12); text: qsTr("Se borrará la app y sus datos.") }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: px(10)
                Rectangle { width: px(120); height: px(30); radius: px(15); color: Theme.fill
                            Text { anchors.centerIn: parent; text: qsTr("Cancelar"); color: Theme.label; font.family: Theme.font; font.pixelSize: px(13) }
                            MouseArea { anchors.fill: parent; onClicked: lp.removing = null } }
                Rectangle { width: px(120); height: px(30); radius: px(15); color: "#FF3B30"
                            Text { anchors.centerIn: parent; text: qsTr("Eliminar"); color: "white"; font.family: Theme.font; font.pixelSize: px(13); font.weight: Font.DemiBold }
                            MouseArea { anchors.fill: parent; onClicked: lp.removeApp(lp.removing) } }
            }
        }
    }
}
